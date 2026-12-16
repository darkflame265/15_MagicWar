#include "../../native/independent_battle_core.hpp"
#include <cassert>
#include <iostream>
#include <map>
using namespace IndependentBattle;
static std::vector<UnitInit> roster(bool undead){
 return {{1,0,Knight,0,0,undead,{500,400},{1,0},1000,24},
 {2,1,Mage,1,0,false,{690,400},{-1,0},1000,16},
 {3,1,Mage,2,0,false,{940,400},{-1,0},1000,16},
 {4,1,Mage,3,0,false,{1230,400},{-1,0},1000,16}};
}
int main(){
 Core a,b;auto units=roster(true);
 assert(a.setup(units,{0,0},{1800,800},false,true,true));
 assert(b.setup(units,{0,0},{1800,800},false,true,true));
 uint64_t first=0,rest=0;int legs=0,rest_samples=0;Vec rest_at{};
 std::map<int64_t,int> hits;int travel_ticks=0;
 for(int t=0;t<310;++t){
  a.step();b.step();auto s=a.snapshot();assert(s.hash==b.snapshot().hash);
  auto p=s.units[0];
  if(p.special_action==2&&!first)first=s.tick;
  if(p.knight_combo_count>legs){legs=p.knight_combo_count;std::cout<<"leg "<<legs<<" tick "<<s.tick<<"\n";}
  if(p.special_action==4){assert(p.velocity.length()<=1200.1f);++travel_ticks;}
  if(p.special_action==8){
   assert(p.knight_combo_completed==3);
   ++rest_samples;
   if(!rest){rest=s.tick;rest_at=p.position;}
   assert((p.position-rest_at).length()<.01f&&p.velocity.length()<.01f);
  }
  for(const auto& e:s.events)if(e.kind==Damage&&e.source==1&&(!rest||s.tick==rest)&&p.knight_combo_count>0){
   ++hits[e.target];assert(e.value<=5.01f);
  }
 }
 std::cout<<"legs="<<legs<<" rest="<<rest<<" first="<<first<<" active="<<travel_ticks<<"\n";
 assert(legs==3&&rest>first&&rest-first==143);
 assert(travel_ticks==51); // final tick of each leg already publishes next state
 assert(rest_samples==151&&a.snapshot().tick>=rest+150);
 Core wall;assert(wall.setup(units,{0,0},{1800,800},false,true,true));
 wall.set_terrain({{780,0},{780,800}},true,true,true);
 bool touched_wall=false;
 for(int t=0;t<310;++t){
  wall.step();auto p=wall.snapshot().units[0];
  assert(p.position.x<=756.1f);
  assert(p.special_action!=8||p.knight_combo_completed==3);
  if(p.knight_combo_reason==2)touched_wall=true;
 }
 assert(touched_wall);
 Core stun;auto enemies=roster(false);enemies[0].team=1;for(int i=1;i<4;++i)enemies[i].team=0;
 assert(stun.setup(enemies,{0,0},{1800,800},false,true,true));
 bool interrupted=false,resumed=false,rested=false;
 for(int t=0;t<380;++t){
  stun.step();auto p=stun.snapshot().units[0];
  assert(p.special_action!=8||p.knight_combo_completed==3);
  if(!interrupted&&p.special_action==4){
   auto deadline=p.knight_combo_ready;
   stun.step({{LightningField,0,0,{},p.position}});
   auto q=stun.snapshot().units[0];
   assert(q.special_action==9&&q.knight_combo_ready==deadline&&(q.position-p.position).length()<.01f);
   interrupted=true;
  }else if(interrupted&&p.special_action==4)resumed=true;
  if(interrupted&&p.special_action==8)rested=true;
 }
 assert(interrupted&&resumed&&rested);
 // A lone player can be struck by each of the three legs, with repeat
 // damage reduced rather than stacking full damage.
 Core duel;
 std::vector<UnitInit> knight={{1,1,Knight,0,0,false,{500,400},{1,0},1000,24}};
 assert(duel.setup(knight,{0,0},{1800,800},false,true,true));
 duel.step({{PlayerInit,0,1000,{16,0},{690,400}}});
 int max_leg=0;float hp=1000;
 for(int t=0;t<150;++t){
  duel.step();auto frame=duel.snapshot();
  max_leg=std::max(max_leg,frame.units[0].knight_combo_count);
  hp=frame.player_hp;
 }
 std::cout<<"player combo damage "<<1000-hp<<" legs "<<max_leg<<"\n";
 assert(max_leg==3&&hp==980.f);
 // Death cancels the combo; resurrection cannot refresh the 10s cooldown.
 Core revived;assert(revived.setup(units,{0,0},{1800,800},false,true,true));
 bool checked=false;
 for(int t=0;t<90;++t){
  revived.step();auto p=revived.snapshot().units[0];if(p.special_action!=4)continue;
  auto deadline=p.knight_combo_ready;
  revived.step({{Hit,1,5000,{1,0},p.position}});
  assert(revived.snapshot().units[0].hp<=0.f);
  revived.step({{Raise,1,0,{},{}}});
  auto q=revived.snapshot().units[0];assert(q.hp>0&&q.special_action==0&&q.knight_combo_ready==deadline);
  checked=true;break;
 }
 assert(checked);
 // Shield interrupts one leg, not the remaining sequence.
 Core guard;auto shield=units;shield.resize(2);shield[1].role=Shield;
 assert(guard.setup(shield,{0,0},{1800,800},false,true,true));
 bool guarded=false,continued=false;
 for(int t=0;t<320;++t){
  guard.step();auto p=guard.snapshot().units[0];
  assert(p.special_action!=8||p.knight_combo_completed==3);
  if(p.knight_combo_reason==3)guarded=true;
  if(guarded&&p.knight_combo_count>=2)continued=true;
 }
 assert(guarded&&continued);
 std::cout<<"PASS knight triple combo, rest, repeat damage, wall, shield, stun, revive, deterministic replay\n";
}
