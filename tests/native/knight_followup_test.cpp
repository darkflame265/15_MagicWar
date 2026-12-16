#include "../../native/independent_battle_core.hpp"
#include <cassert>
#include <iostream>
using namespace IndependentBattle;
static void distant_player(float gap){
 Core c;std::vector<UnitInit> roster={{1,1,Knight,0,0,false,{500,400},{1,0},1000,24}};
 assert(c.setup(roster,{0,0},{3200,900},false,true,true));
 c.step({{PlayerInit,0,1000,{16,0},{690,400}}});
 bool shifted=false;int legs=0;float first_end=0,third_end=0;
 for(int t=0;t<220;++t){
  auto p=c.snapshot().units[0];
  if(!shifted&&p.knight_combo_count==1&&p.special_action==4){
   const Vec remote={860+gap,400};
   c.step({{PlayerBody,0,16,{},remote}});shifted=true;
  }else c.step();
  auto q=c.snapshot().units[0];legs=std::max(legs,q.knight_combo_count);assert(q.special_action!=8||q.knight_combo_completed==3);
  if(q.special_action==2&&q.knight_combo_count==1)first_end=q.position.x;
  if(q.special_action==8){third_end=q.position.x;break;}
 }
 std::cout<<"remote player gap "<<gap<<" legs "<<legs<<" advance "<<third_end-first_end<<"\n";
 assert(shifted&&legs==3&&first_end>850&&third_end-first_end>500);
}
static void remote_soldier(bool kill_during_windup){
 Core c;std::vector<UnitInit> roster={
 {1,0,Knight,0,0,true,{500,400},{1,0},1000,24},
 {2,1,Mage,1,0,false,{690,400},{-1,0},kill_during_windup?1000.f:1.f,16},
 {3,1,Mage,2,0,false,{1900,400},{-1,0},1000,16}};
 assert(c.setup(roster,{0,0},{3200,900},false,true,true));
 bool killed=false;int legs=0;float end=0;
 for(int t=0;t<220;++t){
  auto s=c.snapshot();auto p=s.units[0];
  if(kill_during_windup&&!killed&&p.special_action==2&&p.knight_combo_count==1){
   c.step({{Hit,2,5000,{1,0},s.units[1].position}});killed=true;
  }else c.step();
  auto q=c.snapshot().units[0];legs=std::max(legs,q.knight_combo_count);assert(q.special_action!=8||q.knight_combo_completed==3);
  if(q.special_action==8){end=q.position.x;break;}
 }
 std::cout<<"remote soldier legs "<<legs<<" end "<<end<<" killed in windup "<<killed<<"\n";
 assert(legs==3&&end>1100);
 if(kill_during_windup)assert(killed);
}
static void route_and_locked_target(){
 // A wall separates the remote enemy. The first charge still ends on
 // the near side; a followup may move only along a safe director hop.
 Core c;std::vector<UnitInit> units={
 {1,0,Knight,0,0,true,{500,400},{1,0},1000,24},
 {2,1,Mage,1,0,false,{690,400},{-1,0},1,16},
 {3,1,Mage,2,0,false,{1600,400},{-1,0},1000,16}};
 assert(c.setup(units,{0,0},{2400,1000},false,true,true));
 c.set_terrain({{1000,0},{1000,650}},true,true,true);
 bool follow=false;float moved=0;Vec anchor{};
 for(int t=0;t<220;++t){
  c.step();auto p=c.snapshot().units[0];
  assert(p.position.x<=976.1f||p.position.y>=673.9f);
  if(!follow&&p.special_action==2&&p.knight_combo_count==1){follow=true;anchor=p.position;}
  if(follow&&p.knight_combo_count>=2)moved=std::max(moved,(p.position-anchor).length());
  if(p.special_action==8)break;
 }
 std::cout<<"route follow "<<follow<<" movement "<<moved<<"\n";
 assert(follow&&moved>16.f);
 // A dead target after the final 9-tick lock cannot turn a committed charge.
 Core locked;auto open=units;open[1].hp=1000;
 assert(locked.setup(open,{0,0},{2400,1000},false,true,true));
 bool killed=false,continued=false;Vec axis{};
 for(int t=0;t<150;++t){
  auto snap=locked.snapshot();auto p=snap.units[0];
  if(!killed&&p.special_action==2&&p.knight_combo_count==1&&p.special_locked){
   axis=p.special_axis;locked.step({{Hit,2,5000,{1,0},snap.units[1].position}});killed=true;
  }else locked.step();
  auto q=locked.snapshot().units[0];
  if(killed&&q.knight_combo_count==2&&q.special_action==4){assert(q.special_axis.dot(axis)>.999f);continued=true;break;}
 }
 assert(killed&&continued);
}
static void no_false_completion(){
 std::vector<UnitInit> units={{1,0,Knight,0,0,true,{500,400},{1,0},1000,24},
 {2,1,Mage,1,0,false,{690,400},{-1,0},1000,16}};
 Core blocked;assert(blocked.setup(units,{0,0},{1800,800},false,true,true));
 bool wall_set=false,attempted=false;
 for(int t=0;t<280;++t){
  auto p=blocked.snapshot().units[0];
  if(!wall_set&&p.special_action==2&&p.special_locked){
   // Insert a wall at the leading contact radius AFTER direction lock.
   blocked.set_terrain({{p.position.x+24,0},{p.position.x+24,800}},true,true,true);
   wall_set=true;
  }
  blocked.step();auto q=blocked.snapshot().units[0];
  assert(q.special_action!=8||q.knight_combo_completed==3);
  if(wall_set&&q.knight_combo_reason==2&&!attempted){
   assert(q.knight_combo_completed==0);attempted=true;
  }
 }
 assert(wall_set&&attempted);
 // Enemy wiped out: no purposeless movement or premature 2.5s rest.
 Core empty;units[1].hp=1;
 assert(empty.setup(units,{0,0},{1800,800},false,true,true));
 bool cleared=false;
 for(int t=0;t<250;++t){
  empty.step();auto s=empty.snapshot();auto p=s.units[0];
  assert(p.special_action!=8||p.knight_combo_completed==3);
  if(s.units[1].hp<=0&&p.special_action==0){cleared=true;break;}
 }
 assert(cleared);
 std::cout<<"PASS zero-step does not count, enemy wipe cancels without rest\n";
}
int main(){
 distant_player(500);distant_player(1000);
 remote_soldier(false);remote_soldier(true);route_and_locked_target();no_false_completion();
 std::cout<<"PASS remote followups and dead-target reselection\n";
}
