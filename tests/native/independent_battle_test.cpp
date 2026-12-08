#include "../../native/independent_battle_runner.hpp"
#include <cassert>
#include <iostream>
#include <chrono>
#include <iomanip>
#include <thread>
using namespace IndependentBattle;
static std::vector<UnitInit> roster(int n){
 std::vector<UnitInit> result;int64_t id=1;
 const int roles[]={6,0,1,2,3};
 const int sizes[]={16,8,8,8,3};
 const float health[]={1,14.4f,8.6f,7.6f,7.6f};
 for(int team=0;team<2;++team){
  int left=n/2,group=0;
  while(left>0){
   int r=group%5,amount=std::min(left,sizes[r]);
   for(int i=0;i<amount;++i){
    float x=1200+(team==0?-240.f:240.f)+(team==0?-1.f:1.f)*(group/6*105.f+i/5*40.f);
    float y=170+float(group%6)*130+(i%5-2)*41;
    result.push_back({id++,team,roles[r],group+team*1000,i,team==0||roles[r]==6,{x,y},{team==0?1.f:-1.f,0},health[r],roles[r]==0?17.f:16.f});
   }
   left-=amount;++group;
  }
 }
 return result;
}
static void check_events(){
 Core c;std::vector<UnitInit> units={
  {1,0,Shield,0,0,false,{100,100},{1,0},14.4f,17},
  {2,1,Skeleton,1,0,true,{900,900},{-1,0},1,16}
 };
 assert(c.setup(units,{0,0},{1200,1200},false));
 c.step({{Hit,1,10,{-1,0}}});
 auto s=c.snapshot();assert(s.units[0].guarded&&std::abs(s.units[0].hp-12.4f)<.001f);
 c.step({{Restore,1,100,{}}});assert(c.snapshot().units[0].hp==14.4f);
 c.step({{Hit,2,5,{1,0}}});assert(c.snapshot().units[1].hp==0);
 c.step({{Raise,2,0,{}}});s=c.snapshot();assert(s.units[1].hp==1&&!s.units[1].active);
 for(int i=0;i<26;++i)c.step();assert(c.snapshot().units[1].active);
 auto a=ProjectileContact::circle(Vec{0,0},Vec{20,0},Vec{10,0},2.f);assert(std::abs(a-.4f)<.00001f);
 assert(std::isinf(ProjectileContact::circle(Vec{0,0},Vec{-20,0},Vec{10,0},2.f)));
 const Vec center{100,100},facing{1,0};
 const float shield_edge=ProjectileContact::shield(Vec{130,116},Vec{90,116},center,facing);
 assert(std::abs(shield_edge-.2875f)<.00001f);
 assert(std::isinf(ProjectileContact::shield(Vec{90,116},Vec{130,116},center,facing)));
 assert(std::isinf(ProjectileContact::shield(Vec{130,123},Vec{90,123},center,facing)));
 const float body=ProjectileContact::circle(Vec{130,100},Vec{-40,0},center,16.f+ProjectileContact::bullet_radius);
 assert(std::abs(body-.2625f)<.00001f);
 Core player_trial;
 assert(player_trial.setup(units,{0,0},{1200,1200},false));
 player_trial.step({{PlayerShot,0,3,{1,0},{875,900}}});
 assert(player_trial.snapshot().units[1].hp==0.f);
 assert(player_trial.snapshot().event_counts[Damage]==1);
 assert(!c.setup({units[0],units[0]},{0,0},{1200,1200},false));
 std::cout<<"PASS: guarded integer damage, heal, death, delayed raise, swept projectile contact, duplicate ID rejection\n";
}
static void compare(int n){
 auto units=roster(n);Vec low{0,0},high{2400+float(n/100)*100,1080};
 Runner serial,threaded;assert(serial.setup(units,low,high,true,false));assert(threaded.setup(units,low,high,true,true));
 auto initial=threaded.read();assert(initial&&initial->tick==0&&initial->units.size()==size_t(n));auto oldhash=initial->hash;
 constexpr int ticks=1200;
 std::vector<uint64_t> hashes;hashes.reserve(ticks+1);
 std::vector<Event> all_serial,all_async;
 for(int i=1;i<=ticks;++i){
  std::vector<Command> cmd;
  if(i%113==0)cmd.push_back({Hit,units[i%units.size()].id,3,{1,0}});
  assert(serial.submit(cmd));hashes.push_back(serial.read()->hash);
  auto e=serial.take_events();all_serial.insert(all_serial.end(),e.begin(),e.end());
  while(!threaded.submit(cmd))std::this_thread::yield();
  // Read an immutable older snapshot while the worker computes.
  auto snap=threaded.read();assert(snap&&snap->tick<=uint64_t(i));
  if(snap->tick>0)assert(snap->hash==hashes[snap->tick-1]);
  if(i%11==0){auto e=threaded.take_events();all_async.insert(all_async.end(),e.begin(),e.end());}
 }
 threaded.drain();auto tail=threaded.take_events();all_async.insert(all_async.end(),tail.begin(),tail.end());
 auto a=serial.read(),b=threaded.read();assert(a->tick==ticks&&b->tick==ticks&&a->hash==b->hash);
 assert(initial->tick==0&&initial->hash==oldhash);
 assert(all_serial.size()==all_async.size());
 for(size_t i=0;i<all_serial.size();++i){
  const auto&x=all_serial[i];const auto&y=all_async[i];
  assert(x.tick==y.tick&&x.kind==y.kind&&x.source==y.source&&x.target==y.target&&x.value==y.value&&x.point.x==y.point.x&&x.point.y==y.point.y);
 }
 assert(a->event_counts[Shot]>0&&a->event_counts[Damage]>0&&a->event_counts[Death]>0&&a->event_counts[Replenish]>0);
 auto x=serial.stats(),y=threaded.stats();
 std::cout<<std::fixed<<std::setprecision(3)<<"PASS "<<n<<" units "<<ticks<<" ticks checksum "<<a->hash<<" events "<<all_serial.size()
  <<" serial_compute_mean_ms="<<double(x.compute_us)/ticks/1000<<" serial_max_ms="<<double(x.compute_max_us)/1000
  <<" worker_compute_mean_ms="<<double(y.compute_us)/ticks/1000<<" worker_max_ms="<<double(y.compute_max_us)/1000
  <<" publish_mean_ms="<<double(y.publish_us)/ticks/1000<<" max_queue="<<y.max_backlog<<" copy_on_write="<<y.buffer_reallocations<<"\n";
}
static void check_terrain(){
 const std::vector<UnitInit> units={
  {1,0,Skeleton,0,0,true,{100,200},{1,0},10,16},
  {2,1,Skeleton,1,0,true,{300,200},{-1,0},10,16}
 };
 Core blocked,open;
 assert(blocked.setup(units,{0,0},{600,600},false));
 assert(open.setup(units,{0,0},{600,600},false));
 blocked.set_terrain({{200,40},{200,360}});
 for(int i=0;i<160;++i){blocked.step();open.step();}
 auto s=blocked.snapshot();
 assert(s.units[0].position.x>150.f&&s.units[0].position.x<=184.01f);
 assert(s.units[1].position.x>=215.99f&&s.units[1].position.x<250.f);
 assert(open.snapshot().event_counts[Damage]>0);
 Core routed;
 assert(routed.setup(units,{0,0},{600,600},false));
 routed.set_terrain({{135,40},{135,360}},true);
 bool reached_end=false;
 for(int i=0;i<450;++i){
  routed.step();
  const auto frame=routed.snapshot();
  for(const auto& unit:frame.units) if(unit.position.y>376.f)reached_end=true;
 }
 auto routed_result=routed.snapshot();
 assert(reached_end&&routed_result.detour_found>0);
 assert(routed_result.event_counts[Damage]>0);
 std::cout<<"PASS: native army movement stops at terrain with body clearance\n";
}
static void check_terrain_combat(){
 const std::vector<UnitInit> units={
  {1,0,Skeleton,0,0,true,{181,200},{1,0},10,16},
  {2,1,Skeleton,1,0,true,{219,200},{-1,0},10,16}
 };
 Core separated;
 assert(separated.setup(units,{0,0},{600,600},false));
 separated.set_terrain({{200,40},{200,360}},true,true);
 separated.step({{PlayerShot,0,4,{1,0},{185,200}}});
 for(int i=0;i<120;++i)separated.step();
 const auto blocked=separated.snapshot();
 assert(blocked.terrain_projectile_blocks==1);
 assert(blocked.terrain_melee_blocks>0);
 assert(blocked.event_counts[Damage]==0);
 Core exposed;
 assert(exposed.setup(units,{0,0},{600,600},false));
 exposed.set_terrain({{245,40},{245,360}},true,true);
 exposed.step({{PlayerShot,0,4,{1,0},{193,200}}});
 assert(exposed.snapshot().event_counts[Damage]==1);
 assert(exposed.snapshot().terrain_projectile_blocks==0);
 std::cout<<"PASS: terrain blocks melee and shots, earliest body hit still wins\n";
}
static void check_player_collision(){
 const std::vector<UnitInit> units={
  {1,0,Archer,0,0,false,{80,200},{1,0},10,16},
  {2,1,Archer,1,0,false,{300,200},{-1,0},10,16}
 };
 Core exposed,covered;
 assert(exposed.setup(units,{0,0},{600,600},false));
 assert(covered.setup(units,{0,0},{600,600},false));
 covered.set_terrain({{240,40},{240,360}},true,true);
 const Command player{PlayerBody,0,14,{},Vec{180,200}};
 for(int i=0;i<90;++i){exposed.step({player});covered.step({player});}
 assert(exposed.snapshot().player_hp==19.f);
 assert(covered.snapshot().player_hp==20.f);
 assert(covered.snapshot().terrain_projectile_blocks>0);
 std::cout<<"PASS: hostile shots hit player, cover intercepts first\n";
}
static void check_tactical_motion(){
 Core crowd;
 const std::vector<UnitInit> grouped={
  {1,0,Skeleton,0,0,true,{120,200},{1,0},20,16},
  {2,0,Skeleton,1,0,true,{120,200},{1,0},20,16},
  {3,1,Skeleton,2,0,true,{390,200},{-1,0},20,16}
 };
 assert(crowd.setup(grouped,{0,0},{600,600},false));
 crowd.set_terrain({},false,false,true);
 for(int i=0;i<85;++i)crowd.step();
 const auto opened=crowd.snapshot();
 assert((opened.units[0].position-opened.units[1].position).length()>16.f);
 assert(std::abs(opened.units[0].position.y-opened.units[1].position.y)>8.f);

 Core close_wall;
 const std::vector<UnitInit> melee={
  {1,0,Skeleton,0,0,true,{181,200},{1,0},30,16},
  {2,1,Skeleton,1,0,true,{219,200},{-1,0},30,16}
 };
 assert(close_wall.setup(melee,{0,0},{600,600},false));
 close_wall.set_terrain({{200,180},{200,220}},true,true,true);
 for(int i=0;i<210;++i)close_wall.step();
 assert(close_wall.snapshot().detour_found>0);
 assert(close_wall.snapshot().event_counts[Damage]>0);

 Core archers;
 const std::vector<UnitInit> ranged={
  {1,0,Archer,0,0,false,{120,200},{1,0},20,16},
  {2,1,Archer,1,0,false,{280,200},{-1,0},20,16}
 };
 assert(archers.setup(ranged,{0,0},{600,600},false));
 archers.set_terrain({{200,165},{200,235}},true,true,true);
 for(int i=0;i<150;++i)archers.step();
 const auto firing=archers.snapshot();
 assert(std::abs(firing.units[0].position.y-200.f)>35.f);
 assert(firing.event_counts[Shot]>0&&firing.event_counts[Damage]>0);
 std::cout<<"PASS: mixed-squad spacing, melee wall detour, and ranged relocation\n";
}
int main(){check_events();check_terrain();check_terrain_combat();check_player_collision();check_tactical_motion();for(int n:{200,500,1000})compare(n);return 0;}
