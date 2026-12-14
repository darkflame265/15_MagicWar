// Bounded same-input movement comparison; no renderer or large stress run.
#define MAGICWAR_CROWD_TEST
#include "independent_battle_core.hpp"
#include <windows.h>
#include <iostream>
#include <iomanip>
using namespace IndependentBattle;
struct Case {const char* name;int count;float spacing;bool terrain;};
uint64_t cycles(){ULONG64 result=0;if(!QueryThreadCycleTime(GetCurrentThread(),&result))return 0;return result;}
std::vector<UnitInit> roster(const Case& c){
 std::vector<UnitInit> units;
 const int roles[]={Warrior,Shield,Archer,Mage,Cleric,Giant,Knight};
 int half=c.count/2,cols=std::max(1,int(std::sqrt(float(half))));
 for(int t=0;t<2;++t)for(int k=0;k<half;++k){
  float x=640+(t?1:-1)*(34+(k%cols)*c.spacing);
  float y=360+((k/cols)-(half/cols)*.5f)*c.spacing;
  if(k%29==0&&k>0){x=units.back().position.x;y=units.back().position.y;}
  units.push_back({int64_t(units.size()+1),t,roles[k%7],k/5,k%5,t==0,{x,y},{t?-1.f:1.f,0},10000.f,k%7==5?26.f:14.f});
 }
 return units;
}
bool init(Core& core,const Case& c,bool candidate,bool count=false){
 core.test_crowd_policy(candidate);core.test_crowd_counting(count);
 if(!core.setup(roster(c),{-128,-128},{1408,848},false,true,true))return false;
 std::vector<Vec> terrain;
 if(c.terrain)terrain={{640,110},{640,285},{640,435},{640,610},{400,175},{520,175}};
 core.set_terrain(terrain,true,true,true);
 return true;
}
std::vector<Command> input(const Case& c,int tick){
 std::vector<Command> cmd;
 if(tick==0)cmd.push_back({PlayerInit,0,10000,{14,0},{640,360}});
 if(tick==30)for(int id=1;id<=3;++id)cmd.push_back({Hit,id,10001,{1,0}});
 if(tick==65)cmd.push_back({PlayerRaise,0,0,{}, {640,360}});
 if(tick==15||tick==75)cmd.push_back({LightningField,0,0,{}, {720,350}});
 if(tick%24==0)cmd.push_back({PlayerShot,0,2,{1,0},{640,360}});
 return cmd;
}
bool same(const Snapshot&a,const Snapshot&b){
 if(a.hash!=b.hash||a.event_counts!=b.event_counts||a.units.size()!=b.units.size()||a.events.size()!=b.events.size()||a.bullets.size()!=b.bullets.size())return false;
 for(size_t i=0;i<a.units.size();++i){
  const auto& x=a.units[i];const auto& y=b.units[i];
  if(x.position.x!=y.position.x||x.position.y!=y.position.y||x.velocity.x!=y.velocity.x||x.velocity.y!=y.velocity.y||x.hp!=y.hp||x.active!=y.active)return false;
 }
 for(size_t i=0;i<a.events.size();++i){
  const auto& x=a.events[i];const auto& y=b.events[i];
  if(x.kind!=y.kind||x.source!=y.source||x.target!=y.target||x.value!=y.value||x.point.x!=y.point.x||x.point.y!=y.point.y)return false;
 }
 return true;
}
int main(){
 bool ok=true;
 const Case cases[]={{"small",32,35,false},{"normal",82,36,false},{"dense",160,22,false},{"dense_terrain",256,20,true}};
 for(const auto& c:cases){
  for(int run=0;run<4;++run){
   Core core[2];if(!init(core[0],c,false)||!init(core[1],c,true))return 2;
   uint64_t totals[2]={};Snapshot snaps[2];int mismatches=0;
   for(int tick=0;tick<180;++tick){
    auto cmd=input(c,tick);
    for(int k=0;k<2;++k){
     int mode=(tick+k+run)%2;
     auto start=cycles();core[mode].step(cmd);auto end=cycles();
     if(!start||end<start)return 3;
     if(tick>=20)totals[mode]+=end-start;
     core[mode].snapshot_into(snaps[mode]);
    }
    if(!same(snaps[0],snaps[1]))++mismatches;
   }
   ok=ok&&!mismatches;
   std::cout<<"CROWD_PAIR {\"case\":\""<<c.name<<"\",\"units\":"<<c.count<<",\"run\":"<<run+1<<",\"ticks\":180,\"timed_ticks\":160,\"mismatches\":"<<mismatches<<",\"reference_cycles\":"<<totals[0]<<",\"candidate_cycles\":"<<totals[1]<<"}\n";
  }
  if(c.count>=128){
   Core core[2];if(!init(core[0],c,false,true)||!init(core[1],c,true,true))return 2;
   int mismatches=0;Snapshot s[2];
   for(int t=0;t<120;++t){auto cmd=input(c,t);for(int m=0;m<2;++m){core[m].step(cmd);core[m].snapshot_into(s[m]);}if(!same(s[0],s[1]))++mismatches;}
   auto a=core[0].test_crowd_counts(),b=core[1].test_crowd_counts();
   // Separate direct oracle, no effect on timed production grid.
   Core oracle;if(!init(oracle,c,true))return 2;
   int oracle_fail=0;
   for(int t=0;t<30;++t){oracle.step(input(c,t));if(!oracle.test_crowd_oracle())++oracle_fail;}
   ok=ok&&!mismatches&&!oracle_fail&&b[1]>0&&b[2]<a[3];
   std::cout<<"CROWD_WORK {\"case\":\""<<c.name<<"\",\"reference_links\":"<<a[3]<<",\"candidate_links\":"<<b[2]<<",\"builds\":"<<b[0]<<",\"reuses\":"<<b[1]<<",\"skipped_entries\":"<<b[4]<<",\"mismatches\":"<<mismatches<<",\"oracle_failures\":"<<oracle_fail<<"}\n";
   // Compare the crowd kernel including grid rebuild, at the same
   // successive live states. This intentionally queries every living unit;
   // full tick above is the representative end-to-end result.
   Core kernel;if(!init(kernel,c,true))return 2;
   uint64_t kt[2]={};int kernel_mismatch=0;
   for(int t=0;t<120;++t){
    kernel.step(input(c,t));
    uint64_t sums[2]={};
    for(int k=0;k<2;++k){
     int mode=(t+k)%2;auto start=cycles();
     sums[mode]=kernel.test_crowd_kernel(mode==1);
     auto end=cycles();if(!start||end<start)return 3;
     if(t>=10)kt[mode]+=end-start;
    }
    if(sums[0]!=sums[1])++kernel_mismatch;
   }
   ok=ok&&!kernel_mismatch;
   std::cout<<"CROWD_KERNEL {\"case\":\""<<c.name<<"\",\"timed_ticks\":110,\"reference_cycles\":"<<kt[0]<<",\"candidate_cycles\":"<<kt[1]<<",\"mismatches\":"<<kernel_mismatch<<"}\n";
  }
 }
 // Float boundary oracle for movement-limit fast path.
 uint32_t random=20261214u;int limit_checks=0,limit_failures=0;
 for(float m:{0.f,.001f,1150.f*DT,62.f,170.f,263.f,1e10f}){
  for(int k=0;k<4096;++k){
   random=1664525u*random+1013904223u;float angle=float(random>>8)/16777216.f*6.2831853f;
   const float length=k%4==0?m:k%4==1?std::nextafter(m,0.f):k%4==2?std::nextafter(m,INF):m*.5f;
   Vec v{std::cos(angle)*length,std::sin(angle)*length};
   ++limit_checks;if(!Core::test_movement_limit(v,m))++limit_failures;
  }
 }
 ok=ok&&!limit_failures;
 std::cout<<"CROWD_LIMIT checks="<<limit_checks<<" mismatches="<<limit_failures<<"\n";
 std::cout<<"CROWD_PREFIX pass="<<ok<<"\n";
 return ok?0:1;
}
