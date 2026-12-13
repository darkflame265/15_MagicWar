#define MAGICWAR_MAGE_TEST
#include "../native/independent_battle_core.hpp"
#include <iostream>
#include <map>
#include <vector>
using namespace IndependentBattle;
int checks=0,fails=0;
void check(bool ok,const char* label){++checks;if(!ok)++fails;std::cout<<(ok?"PASS ":"FAIL ")<<label<<"\n";}
UnitInit body(int id,int team,int role,float x,float y,Vec facing={-1,0}){
 return {id,team,role,id,0,false,{x,y},facing,100,14};
}
Command init(Vec p){Command c{PlayerInit,0,100,{14,0}};c.origin=p;return c;}
void contacts(){
 for(int kind:{1,2}){
  Core c;std::vector<UnitInit> u;
  for(int i=0;i<4;++i)u.push_back(body(i+1,1,Traveler,300+70*i,400));
  check(c.setup(u,{0,0},{1600,1000},false,true,true),"contact setup");
  c.step({init({50,50})});
  c.test_mage_orb({200,400},{565,0},0,kind);
  for(int t=0;t<65;++t)c.step({});
  auto s=c.snapshot();
  for(int j=0;j<4;++j)check(s.units[j].hp==(j<(kind==1?3:1)?98.f:100.f),"bounded unique body damage");
  check(s.bullets.empty(),"orb consumed at contact limit");
 }
 // Multiple bodies crossed during the same simulation tick.
 Core c;std::vector<UnitInit> u;
 for(int i=0;i<4;++i)u.push_back(body(i+1,1,Traveler,300+55*i,400));
 c.setup(u,{0,0},{1600,1000},false,true,true);c.step({init({50,50})});
 c.test_mage_orb({220,400},{18000,0},0);
 c.step({});auto s=c.snapshot();
 check(s.units[0].hp==98&&s.units[1].hp==98&&s.units[2].hp==98&&s.units[3].hp==100,"same-tick nearest three");
 Core wall;wall.setup(u,{0,0},{1600,1000},false,true,true);
 wall.set_terrain({{390,200},{390,600}},true,true,true);wall.step({init({50,50})});
 wall.test_mage_orb({220,400},{18000,0},0);wall.step({});s=wall.snapshot();
 check(s.units[0].hp==98&&s.units[1].hp==98&&s.units[2].hp==100&&s.bullets.empty(),"wall stops remaining penetration");
 Core guard;u[1].role=Shield;u[1].facing={-1,0};guard.setup(u,{0,0},{1600,1000},false,true,true);
 guard.step({init({50,50})});guard.test_mage_orb({220,400},{18000,0},0);guard.step({});s=guard.snapshot();
 check(s.units[0].hp==98&&s.units[1].hp==99&&s.units[2].hp==100&&s.bullets.empty(),"front shield terminates orb");
}
void personal_shield(){
 Core c;auto u=body(1,0,Traveler,300,400);
 c.setup({u},{0,0},{1600,1000},false,true,true);c.step({init({450,400})});
 c.test_mage_orb({220,400},{18000,0},1);
 c.step({{PlayerShield,0,10,{50,0}}});auto s=c.snapshot();
 check(s.units[0].hp==98.f&&s.player_hp==100.f&&s.shield_mana==8.f&&s.bullets.empty(),"RMB shield blocks after preceding body");
}
void firing(bool duel,bool preview){
 Core c;auto mage=body(1,0,Mage,300,500,{1,0});auto target=body(2,1,duel?BossProxy:Traveler,700,500);
 target.hp=10000;
 check(c.setup({mage,target},{0,0},{1800,1000},false,true,true),"firing setup");
 c.step({init({50,50}),{MageProjectilesEnabled,0,preview?1.f:0.f,{}}});
 std::map<int,int> waves;
 int single=0,burst=0,all=0;
 bool shape=true,damage=true;
 for(int t=0;t<1600;++t){
  c.step({});auto s=c.snapshot();
  int n=0;
  if(duel){
   for(const auto&e:s.events)if(e.kind==DuelShot&&e.source==1){++n;shape&=(e.target==(preview?31:0));if(n>=2)damage&=e.value==1;}
  }else{
   for(const auto&b:s.bullets)if(b.source==1&&(b.position-b.previous).length_squared()>0&&b.life>1.57f){
    // Spawn-tick observations only; skip previous tick's projectiles.
    if(b.life>1.58f){++n;shape&=preview?b.mage_kind>0:b.mage_kind==0;if(b.mage_kind==2)damage&=b.damage==1;}
   }
  }
  if(n==1)++single;
  if(n==5){++burst;waves[t]=n;}
  if(n>0)++all;
 }
 std::cout<<"FIRING duel="<<duel<<" preview="<<preview<<" single="<<single<<" waves="<<burst<<"\n";
 check(single>0&&shape&&damage,"normal shot and projectile metadata");
 if(preview){
  check(burst>=3&&burst%3==0,"three five-projectile waves");
  std::vector<int> times;for(auto p:waves)times.push_back(p.first);
  bool cadence=true;for(size_t k=1;k<times.size();++k)if(k%3)cadence&=times[k]-times[k-1]>=12&&times[k]-times[k-1]<=13;
  check(cadence,"wave interval .2 seconds");
  bool cd=true;for(size_t k=3;k<times.size();k+=3)cd&=times[k]-times[k-3]>=600;
  check(cd,"ten-second cooldown");
 }else check(burst==0,"legacy untouched");
}
int main(){contacts();personal_shield();firing(false,true);firing(true,true);firing(false,false);std::cout<<"MAGE_PROJECTILE_TEST checks="<<checks<<" failures="<<fails<<"\n";return fails?1:0;}
