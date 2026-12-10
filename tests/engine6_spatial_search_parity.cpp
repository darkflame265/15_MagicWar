#include <iostream>
#include <iomanip>
#include <string>
#include <numeric>
// Reference is extracted by benchmark_engine6_spatial.py from a committed
// revision into a temporary directory. Both versions use the same compiler.
#define IndependentBattle ReferenceBattle
#include "independent_battle_core_baseline.hpp"
#undef IndependentBattle
#define MAGICWAR_TERRAIN_TEST
#include "independent_battle_core.hpp"
#undef MAGICWAR_TERRAIN_TEST

struct OldApi {using Core=ReferenceBattle::Core;using Unit=ReferenceBattle::UnitInit;using Vec=ReferenceBattle::Vec;using Cmd=ReferenceBattle::Command;using Kind=ReferenceBattle::CommandKind;using Snapshot=ReferenceBattle::Snapshot;};
struct NewApi {using Core=IndependentBattle::Core;using Unit=IndependentBattle::UnitInit;using Vec=IndependentBattle::Vec;using Cmd=IndependentBattle::Command;using Kind=IndependentBattle::CommandKind;using Snapshot=IndependentBattle::Snapshot;};

struct Result {
 std::vector<uint64_t> hash;
 std::vector<double> times, director_ticks;
 uint64_t director_us=0, revive=0, raise_complete=0;
 int raised_by_e=0;
 bool ok=false;
};
template<class API> Result run(int count,float w,float h,int ticks,int deaths,bool terrain,bool only_clerics=false,int edge_count=2){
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
 if(terrain){
  std::vector<Vec> edges;
  if(edge_count==2)edges={Vec{w/2,h*.15f},Vec{w/2,h*.35f},Vec{w/2,h*.65f},Vec{w/2,h*.85f}};
  else for(int n=0;n<edge_count/4;++n){
   const float x=w*(.25f+.5f*float(n%6)/5.f),y=h*(.17f+.66f*float(n/6)/std::max(1,edge_count/24));
   const float dx=12.f+float(n%4)*5.f,dy=16.f+float(n%3)*5.f;
   Vec a{x-dx,y-dy},b{x+dx,y-dy},c{x+dx,y+dy},d{x-dx,y+dy};
   edges.insert(edges.end(),{a,b,b,c,c,d,d,a});
  }
  core.set_terrain(edges,true,true,true);
 }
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
// Direct independent exhaustive-scan oracle, including negative origins,
 // endpoints on cell boundaries, equal-hit duplicate edges and fallbacks.
bool terrain_contacts(){
 using V=IndependentBattle::Vec;
 using Core=IndependentBattle::Core;
 const V lo{-512.f,-256.f},hi{1536.f,1024.f};
 const std::vector<IndependentBattle::UnitInit> units={{1,0,0,0,0,false,V{0,0},V{1,0},20,14},{2,1,0,0,0,false,V{400,0},V{-1,0},20,14}};
 uint32_t state=20261210u;
 auto random=[&](){state=1664525u*state+1013904223u;return float(state>>8)/16777216.f;};
 int checks=0,mismatches=0;
 Core core;
 for(int count:{4,8,48,64,65,72,89,107,180,256,512,513}){
  if(!core.setup(units,lo,hi,false,true,true))return false;
  std::vector<V> edges;
  for(int i=0;i<count;++i){
   V a{lo.x+float((i*3)%17)*128.f,lo.y+float((i*5)%11)*128.f};
   V b=a+V{i%2?0.f:85.f,i%2?91.f:0.f};
   if(i==1){a=edges[0];b=edges[1];} // equal contact must retain index 0
   edges.push_back(a);edges.push_back(b);
  }
  core.set_terrain(edges,true,true,true);
  for(int i=0;i<16000;++i){
   const V a=edges[(i%count)*2];
   const V start=i%4==0?a:V{lo.x-200.f+random()*2450.f,lo.y-200.f+random()*1680.f};
   const V travel=i%7==0?V{}:V{(random()-.5f)*1800.f,(random()-.5f)*1800.f};
   const float radius=i%6==0?0.f:i%6==1?3.5f:i%6==2?14.f:i%6==3?128.f:i%6==4?300.f:1.f;
   const bool escape=i%2==0;
   auto oracle=[&](V from,V step,bool allow_escape){
    float first=IndependentBattle::INF;int edge=-1;
    for(int k=0;k<count;++k){
     V x=edges[k*2],y=edges[k*2+1];const float length=(y-x).length();V axis=(y-x)/length;
     float hit=ProjectileContact::capsule(from,step,x,y,axis,axis.orthogonal(),length,radius);
     if(hit==0.f&&allow_escape){V closest=x+axis*std::clamp((from-x).dot(axis),0.f,length);if((from-closest).dot(step)>0.f)continue;}
     if(hit<first){first=hit;edge=k;}
    }
    return std::make_pair(first,edge);
   };
   auto expected=oracle(start,travel,escape);
   const auto boolean_expected=oracle(start,(start+travel)-start,false).first<=1.f;
   const auto actual=core.terrain_probe(start,travel,radius,escape);
   ++checks;
   if(expected.first!=actual.time||expected.second!=actual.edge||boolean_expected!=actual.blocked)++mismatches;
  }
 }
 std::cout<<"TERRAIN_CONTACT_PARITY checks="<<checks<<" mismatches="<<mismatches<<"\n";
 return mismatches==0&&checks==192000;
}
int main(int argc,char**argv){
 std::cout<<std::fixed<<std::setprecision(6);
 bool pass=true;
 const bool rich=argc>1&&std::string(argv[1])=="--terrain-rich";
 struct Case{int n;float w,h;int ticks,deaths;bool terrain,only_clerics,strict;const char*name;int edges=2;};
 std::vector<Case> cases={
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
 if(rich){
  cases.push_back({5000,1280,720,480,1,true,false,true,"terrain48_compact",48});
  cases.push_back({2000,3840,2160,300,1,true,false,true,"terrain64_spacious",64});
  cases.push_back({1000,1280,720,240,1,true,false,true,"terrain72_indexed",72});
  cases.push_back({42,1920,1080,360,1,true,false,true,"village180",180});
  cases.push_back({2000,1920,1080,240,1,true,false,true,"terrain180_large",180});
  cases.push_back({1000,3840,2160,240,1,true,false,true,"terrain512_indexed",512});
  cases.push_back({200,3840,2160,240,1,true,false,true,"terrain516_fallback",516});
  pass=terrain_contacts();
 }
 for(const auto& c:cases){
  auto a=run<OldApi>(c.n,c.w,c.h,c.ticks,c.deaths,c.terrain,c.only_clerics,c.edges);
  auto b=run<NewApi>(c.n,c.w,c.h,c.ticks,c.deaths,c.terrain,c.only_clerics,c.edges);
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
