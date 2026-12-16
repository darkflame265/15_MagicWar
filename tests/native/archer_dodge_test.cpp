#include "../../native/independent_battle_core.hpp"
#include <cassert>
#include <iostream>
using namespace IndependentBattle;
int main(){
 const std::vector<UnitInit> units={
 {1,0,Archer,0,0,true,{400,300},{-1,0},100,16},
 {2,1,Warrior,1,0,false,{330,300},{1,0},100,16}};
 Core c;assert(c.setup(units,{0,0},{1000,600},false,true,true));
 bool started=false,moved=false,recovered=false;int starts=0,previous=0;
 Vec origin{};float max_distance=0;
 for(int tick=0;tick<150;++tick){
  c.step();auto s=c.snapshot();auto p=s.units[0];
  if(p.archer_dodge_phase==1&&previous!=1){++starts;started=true;origin=p.position;}
  if(p.archer_dodge_phase==2){moved=true;assert(p.fire==-INF);}
  if(p.archer_dodge_phase==3){recovered=true;assert(p.fire==-INF);}
  if(p.archer_dodge_phase)max_distance=std::max(max_distance,(p.position-origin).length());
  previous=p.archer_dodge_phase;
 }
 assert(started&&moved&&recovered&&starts==1&&max_distance<=160.1f&&max_distance>=79.9f);
 Core wall;assert(wall.setup(units,{0,0},{1000,600},false,true,true));
 wall.set_terrain({{450,0},{450,600}},true,true,true);
 for(int t=0;t<90;++t){wall.step();auto p=wall.snapshot().units[0];assert(p.position.x<=434.1f);}
 Core mage;auto same=units;same[0].role=Mage;assert(mage.setup(same,{0,0},{1000,600},false,true,true));
 for(int t=0;t<90;++t){mage.step();assert(mage.snapshot().units[0].archer_dodge_phase==0);}
 // Stun must interrupt the committed action without refunding cooldown.
 Core stunned;auto hostile=units;hostile[0].team=1;hostile[0].undead=false;hostile[1].team=0;
 assert(stunned.setup(hostile,{0,0},{1000,600},false,true,true));
 bool interrupted=false;
 for(int t=0;t<80;++t){
  stunned.step();auto p=stunned.snapshot().units[0];
  if(p.archer_dodge_phase==1){
   const float deadline=p.archer_dodge_ready;
   stunned.step({{LightningField,0,0,{},p.position}});
   auto q=stunned.snapshot().units[0];
   assert(q.stun_until>stunned.snapshot().clock&&q.archer_dodge_phase!=2);
   assert(q.archer_dodge_ready==deadline);
   assert((q.position-p.position).length()<.01f);
   interrupted=true;break;
  }
 }
 assert(interrupted);
 // A fatal hit followed by resurrection must preserve the cooldown.
 Core revived;assert(revived.setup(units,{0,0},{1000,600},false,true,true));
 bool checked_revive=false;
 for(int t=0;t<80;++t){
  revived.step();auto p=revived.snapshot().units[0];
  if(p.archer_dodge_phase==2){
   const float deadline=p.archer_dodge_ready;
   revived.step({{Hit,1,1000,{1,0},p.position}});
   assert(revived.snapshot().units[0].hp<=0.f);
   revived.step({{Raise,1,0,{},{}}});
   auto q=revived.snapshot().units[0];
   assert(q.hp>0&&q.archer_dodge_phase==0&&q.archer_dodge_ready==deadline);
   checked_revive=true;break;
  }
 }
 assert(checked_revive);
 // Two runs with identical commands must stay bit-exact.
 Core x,y;assert(x.setup(units,{0,0},{1000,600},false,true,true));
 assert(y.setup(units,{0,0},{1000,600},false,true,true));
 for(int t=0;t<150;++t){x.step();y.step();assert(x.snapshot().hash==y.snapshot().hash);}
 std::cout<<"PASS stun interruption, revive cooldown preservation, deterministic replay\n";
 std::cout<<"PASS archer emergency dodge, distance "<<max_distance<<", cooldown, wall, mage isolation\n";
}
