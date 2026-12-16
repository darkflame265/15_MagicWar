#include "../../native/independent_battle_core.hpp"
#include <cassert>
#include <iostream>
using namespace IndependentBattle;
struct Result{float hp=0,mana=100;int ticks=0,blocks=0;};
Result run(bool automatic,bool manual=false,bool miss=false,bool wall=false){
 Core c;std::vector<UnitInit> units={{1,1,Archer,0,0,false,{300,400},{1,0},1000,16}};
 assert(c.setup(units,{0,0},{1600,900},false,true,true));
 c.step({{PlayerInit,0,100,{16,0},{650,400}}});
 Result r;bool moved=false;
 for(int n=0;n<125;++n){
  auto before=c.snapshot();
  if(!moved&&!before.bullets.empty()&&(miss||wall)){
   if(wall)c.set_terrain({{500,0},{500,900}},true,true,true);
   else c.step({{PlayerBody,0,16,{}, {650,550}}});
   moved=true;
  }
  c.step({{PlayerShield,0,r.mana,{manual?96.f:0.f,automatic?1.f:0.f}}});
  auto s=c.snapshot();r.hp=s.player_hp;r.mana=s.shield_mana;
  if(s.auto_shield_active)++r.ticks;
  for(auto& e:s.events)if(e.kind==ShieldContact)++r.blocks;
  if(moved&&before.bullets.size()>0&&s.bullets.empty())break;
 }
 return r;
}
int main(){
 auto normal=run(false), automatic=run(true), manual=run(true,true), miss=run(true,false,true), wall=run(true,false,false,true);
 for(auto r:{normal,automatic,manual,miss,wall})std::cout<<"hp "<<r.hp<<" mana "<<r.mana<<" auto ticks "<<r.ticks<<" blocks "<<r.blocks<<"\n";
 assert(normal.hp<100&&normal.ticks==0&&normal.blocks==0);
 assert(automatic.hp==100&&automatic.ticks>0&&automatic.blocks>0);
 assert(manual.hp==100&&manual.ticks==0&&manual.blocks>0);
 assert(miss.ticks==0&&miss.blocks==0);
 assert(wall.ticks==0&&wall.blocks==0);
 std::cout<<"PASS automatic threat, miss, terrain, manual priority\n";
}
