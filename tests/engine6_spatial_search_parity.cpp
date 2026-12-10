#include <iostream>
#include <iomanip>
#include <string>
#include <numeric>
// Reference is extracted by benchmark_engine6_spatial.py from a committed
// revision into a temporary directory. Both versions use the same compiler.
#define IndependentBattle ReferenceBattle
#include "independent_battle_core_baseline.hpp"
#undef IndependentBattle
#include "independent_battle_core.hpp"

struct OldApi {using Core=ReferenceBattle::Core;using Unit=ReferenceBattle::UnitInit;using Vec=ReferenceBattle::Vec;using Cmd=ReferenceBattle::Command;using Kind=ReferenceBattle::CommandKind;using Snapshot=ReferenceBattle::Snapshot;};
struct NewApi {using Core=IndependentBattle::Core;using Unit=IndependentBattle::UnitInit;using Vec=IndependentBattle::Vec;using Cmd=IndependentBattle::Command;using Kind=IndependentBattle::CommandKind;using Snapshot=IndependentBattle::Snapshot;};

struct Result {
 std::vector<uint64_t> hash;
 std::vector<double> times, director_ticks;
 uint64_t director_us=0, revive=0, raise_complete=0;
 int raised_by_e=0;
 bool ok=false;
};
template<class API> Result run(int count,float w,float h,int ticks,int deaths,bool terrain,bool only_clerics=false){
 using Core=typename API::Core;using Unit=typename API::Unit;using Vec=typename API::Vec;
 using Cmd=typename API::Cmd;using Kind=typename API::Kind;using Snapshot=typename API::Snapshot;
 std::vector<Unit> units;
 const int roles[]={6,0,1,2,3};
 const int half=count/2;
 const int cols=std::max(1,int(std::ceil(std::sqrt(float(half)*w/(2*h)))));
 const int rows=(half+cols-1)/cols;
 // Same deterministic role mix for both engines, including grid boundary
 // positions and deliberately crowded / spacious geometry. Not a real map.
 for(int team=0;team<2;++team)for(int i=0;i<half;++i){
  const int role=only_clerics?3:roles[i%5];
  const float x=team*w/2+24+(w/2-48)*(float(i%cols)+.5f)/cols;
  const float y=24+(h-48)*(float(i/cols)+.5f)/rows;
  units.push_back(Unit{int64_t(units.size()+1),team,role,i/5,i%5,team==0,Vec{x,y},Vec{team==0?1.f:-1.f,0.f},10000.f,14.f});
 }
 Core core;Result out;
 if(!core.setup(units,Vec{0,0},Vec{w,h},false,true,true))return out;
 if(terrain)core.set_terrain({Vec{w/2,h*.15f},Vec{w/2,h*.35f},Vec{w/2,h*.65f},Vec{w/2,h*.85f}},true,true,true);
 Snapshot snap;
 for(int tick=0;tick<ticks;++tick){
  std::vector<Cmd> cmd;
  if(tick==0)cmd.push_back({Kind::PlayerInit,0,10000.f,Vec{14.f,0.f},Vec{w/2,h/2}});
  if(tick==60)for(int i=0;i<deaths;++i)
   cmd.push_back({Kind::Hit,int64_t(i*5+1),100000.f,Vec{1,0}});
  if(tick==95&&deaths)cmd.push_back({Kind::PlayerRaise,0,0,Vec{}});
  if(tick%12==0)cmd.push_back({Kind::PlayerShot,0,2.f,Vec{1,0},Vec{w/2,h/2}});
  const auto start=std::chrono::steady_clock::now();
  core.step(cmd);
  const auto end=std::chrono::steady_clock::now();
  double dt=std::chrono::duration<double,std::milli>(end-start).count();
  if(tick>=30){
   out.times.push_back(dt);
   if(tick%6==0)out.director_ticks.push_back(dt);
  }
  core.snapshot_into(snap);
  out.hash.push_back(snap.hash);
  for(const auto&e:snap.events)if(int(e.kind)==12)out.raised_by_e+=int(e.value);
 }
 out.director_us=snap.director_us;
 out.revive=snap.event_counts[4];out.raise_complete=snap.event_counts[12];
 out.ok=true;
 return out;
}
double avg(const std::vector<double>& v){return std::accumulate(v.begin(),v.end(),0.0)/v.size();}
double percentile(std::vector<double> v,double p){std::sort(v.begin(),v.end());return v[size_t(std::ceil(p*v.size()))-1];}
void result_json(const Result&r){
 std::cout<<"{\"mean_ms\":"<<avg(r.times)<<",\"p99_ms\":"<<percentile(r.times,.99)
 <<",\"max_ms\":"<<percentile(r.times,1)<<",\"director_tick_mean_ms\":"<<avg(r.director_ticks)
 <<",\"director_us\":"<<r.director_us<<",\"revive\":"<<r.revive<<",\"raise_complete\":"<<r.raise_complete
 <<",\"raised_by_e\":"<<r.raised_by_e<<",\"last_hash\":\""<<r.hash.back()<<"\"}";
}
int main(){
 std::cout<<std::fixed<<std::setprecision(6);
 bool pass=true;
 struct Case{int n;float w,h;int ticks,deaths;bool terrain,only_clerics,strict;const char*name;};
 const Case cases[]={
  {200,1280,720,240,1,true,false,true,"small"},
  {1000,1280,720,240,1,true,false,true,"medium"},
  {2000,1280,720,240,1,true,false,true,"large"},
  {5000,1280,720,240,1,true,false,true,"compact_5000"},
  {5000,3840,2160,240,1,true,false,true,"spacious_5000"},
  {200,1280,720,120,0,false,true,true,"no_escort"},
  // The authored 1.5ms resurrection budget can spread many graves over
  // different ticks; compare cast completion and counts, not exact tick hash.
  {5000,1280,720,240,40,true,false,false,"compact_raise_40"},
  {5000,3840,2160,240,40,true,false,false,"spacious_raise_40"}
 };
 for(const auto& c:cases){
  auto a=run<OldApi>(c.n,c.w,c.h,c.ticks,c.deaths,c.terrain,c.only_clerics);
  auto b=run<NewApi>(c.n,c.w,c.h,c.ticks,c.deaths,c.terrain,c.only_clerics);
  if(!a.ok||!b.ok){std::cerr<<"setup failed "<<c.name<<"\n";return 2;}
  int first=-1;
  for(int k=0;k<c.ticks;++k)if(a.hash[k]!=b.hash[k]){first=k;break;}
  const int expected_raised=c.w>1280.f?40:0;
  const bool raise_ok=a.raise_complete==b.raise_complete&&b.raise_complete==1&&
   a.revive==b.revive&&a.raised_by_e==b.raised_by_e&&b.raised_by_e==expected_raised;
  bool ok=c.strict?first<0:raise_ok;
  pass=pass&&ok;
  std::cout<<"SPATIAL_CASE {\"case\":\""<<c.name<<"\",\"units\":"<<c.n<<",\"width\":"<<c.w<<",\"height\":"<<c.h<<",\"ticks\":"<<c.ticks<<",\"strict\":"<<(c.strict?"true":"false")<<",\"first_mismatch\":"<<first<<",\"pass\":"<<(ok?"true":"false")<<",\"reference\":";
  result_json(a);std::cout<<",\"candidate\":";result_json(b);std::cout<<"}\n"<<std::flush;
 }
 std::cout<<"SPATIAL_PARITY pass="<<pass<<"\n";
 return pass?0:1;
}
