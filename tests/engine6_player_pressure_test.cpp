// Standalone native campaign test: no Godot, no rendering, deterministic inputs.
#include "../native/independent_battle_core.hpp"
#include <iostream>
#include <string>
#include <cassert>
using namespace IndependentBattle;
int failures=0,checks=0;
void check(bool ok,const char* label){
 ++checks; if(!ok){++failures;std::cout<<"FAIL "<<label<<"\n";}
 else std::cout<<"PASS "<<label<<"\n";
}
std::vector<UnitInit> roster(bool boss=false,int small=0){
 std::vector<UnitInit> units;int64_t id=1;
 auto add=[&](int team,int role,float x,float y,float hp){
  units.push_back({id++,team,role,role,0,team==0,{x,y},{team==0?1.f:-1.f,0},hp,14.f});
 };
 for(int n=0;n<16;++n)add(0,n<8?Shield:n<12?Archer:Knight,600.f+(n%2)*55.f,320.f+float(n/2)*52.f,35.f);
 if(boss){add(1,BossProxy,1250,500,600);return units;}
 if(small){add(1,Knight,1100,500,40);add(1,Archer,1220,500,40);add(1,Mage,1250,550,40);return units;}
 for(int n=0;n<10;++n)add(1,Shield,1100.f+(n%2)*42.f,300.f+float(n/2)*100.f,40.f);
 for(int n=0;n<10;++n)add(1,Knight,1150.f+(n%2)*46.f,325.f+float(n/2)*100.f,40.f);
 for(int n=0;n<12;++n)add(1,Archer,1350.f+(n%2)*45.f,300.f+float(n/2)*83.f,30.f);
 for(int n=0;n<4;++n)add(1,Mage,1450.f,355.f+float(n)*95.f,30.f);
 for(int n=0;n<4;++n)add(1,Cleric,1520.f,355.f+float(n)*95.f,35.f);
 return units;
}
Command init(Vec p,float hp=200.f){Command c{PlayerInit,0,hp,{14,0}};c.origin=p;return c;}
Command body(Vec p){Command c{PlayerBody,0,14.f,{}};c.origin=p;return c;}
Command blink(Vec p){Command c{PlayerBlink,0,0,{}};c.origin=p;return c;}
Command mode(int n){return {PursuitEnabled,0,float(n),{}};}
Snapshot start(Core& c,Vec p,int mode_n=2,bool boss=false,int small=0){
 auto units=roster(boss,small);
 // Durable allied line for state-transition checks, not balance evidence.
 for(auto& u:units)if(u.team==0)u.hp=500.f;
 check(c.setup(units,{0,0},{3200,2200},false,true,true),"native campaign setup");
 c.step({init(p),mode(mode_n)});
 return c.snapshot();
}
int knights(const Snapshot& s){
 int n=0;for(auto& u:s.units)if(u.role==Knight&&(u.pursuing||u.targeting_player))++n;return n;
}
void show(const char* label,const Snapshot& s){
 std::cout<<label<<" pressure="<<s.pressure_level<<" detach="<<s.pursuing<<" local="<<s.pressure_local
 <<" knights="<<knights(s)<<" enemies="<<s.enemies<<" allies="<<s.allies<<" hp="<<s.player_hp<<" shots="<<s.pursuit_shots<<"\n";
}
void knight_rules(){
 check(!PlayerPressure::hunter_role(Knight)&&!PlayerPressure::local_role(Knight),"knight excluded from both pressure pools");
 for(int mode_n:{0,1,2}){
  Core c;
  std::vector<UnitInit> units={{1,1,Knight,0,0,false,{600,500},{-1,0},96,20},
    {2,0,Skeleton,1,0,true,{900,500},{-1,0},500,14}};
  check(c.setup(units,{0,0},{2000,1200},false,true,true),"knight-only setup");
  c.step({init({200,500}),mode(mode_n)});
  // Remove all allied targets before letting the player approach the knight.
  c.step({{Hit,2,10000,{1,0}}});
  auto before=c.snapshot();
  Vec at=before.units[0].position;
  bool moved=false,hurt=false,detached=false;
  for(int i=0;i<240;++i){
   c.step({body({200,500})});
   auto f=c.snapshot();
   const auto& k=f.units[0];
   moved=moved||k.position.x<at.x-50.f;
   hurt=hurt||f.player_hp<200.f;
   detached=detached||k.pursuing;
  }
  check(moved&&hurt&&!detached,"knight attacks lone player without joining pursuit pool");
  c.step({{Raise,2,0,{}}});
  bool resumes=false;
  for(int i=0;i<240;++i){
   c.step({body({100,100})});
   auto f=c.snapshot();
   if(f.units[1].hp<500.f&&f.units[1].hp>0&&f.units[1].active)resumes=true;
  }
  check(resumes,"knight resumes attack on revived ally");
 }
 // A player standing inside an ally-targeted sweep is still vulnerable.
 Core c;std::vector<UnitInit> units={{1,1,Knight,0,0,false,{600,500},{1,0},96,20},
   {2,0,Shield,1,0,true,{660,500},{-1,0},500,17}};
 check(c.setup(units,{0,0},{2000,1200},false,true,true),"incidental sweep fixture");
 c.step({init({600,555}),mode(2)});
 for(int i=0;i<90;++i)c.step({body({600,555})});
 auto f=c.snapshot();
 check(f.player_hp<200.f&&f.units[1].hp<500.f,"ally-targeted sweep retains incidental player damage");
}
void scenarios(){
 Core safe,front,rear,old,small,boss;
 auto a=start(safe,{100,500});show("SAFE",a);
 check(a.pressure_level==0&&a.pursuing==0&&a.pressure_local==0,"safe behind allies: no artificial pursuit");
 auto b=start(front,{810,500});show("FRONT",b);
 check(b.pursuing==0,"front has no fixed quota");
 auto d=start(rear,{1410,540});show("REAR",d);
 check(d.pressure_local>0&&d.pursuing==0,"rear triggers individual response");
 check(d.pressure_local>b.pressure_local,"rear attracts more individual response");
 check(d.pressure_local>18&&d.enemies==40,"no artificial population cap and roster unchanged");
 check(knights(d)==0,"knights never detached");
 auto o=start(old,{100,500},1);show("LEGACY",o);
 check(o.pressure_level==0&&o.pressure_local==0,"legacy mode remains separate");
 auto z=start(small,{1200,500},2,false,1);show("SMALL",z);
 check(z.pressure_level>0&&z.pressure_local==2&&z.pursuing==0,"small encounter local reaction without stripping main force");
 auto x=start(boss,{1200,500},2,true);show("BOSS",x);
 check(x.pressure_level==0&&x.pressure_local==0&&x.pursuing==0,"boss specialist excluded");
 safe.step({blink({1410,540})});a=safe.snapshot();show("BLINK",a);
 check(a.pressure_local>0&&a.pursuing==0,"blink reevaluates immediately");
 int enrolled=d.pressure_local;
 rear.step({blink({100,2000})});d=rear.snapshot();show("WITHDRAW",d);
 check(d.pressure_local<=enrolled&&d.pursuing==0,"withdrawal does not enlist more units");
 for(int tick=0;tick<300;++tick)rear.step({body({100,2000})});
 d=rear.snapshot();show("RETURN",d);
 check(d.pressure_level==0&&d.pursuing==0&&d.pressure_local==0,"distant retreat returns pursuit to main");
 // No re-enrollment flood on fast back-and-forth crossings.
 for(int tick=0;tick<75;++tick){
  Vec p=tick%2?Vec{100,2000}:Vec{1410,540};
  rear.step({blink(p)});
  auto s=rear.snapshot();
  if(s.pursuing!=0||s.pressure_local>s.enemies||s.enemies>40){check(false,"crossing churn bound");return;}
 }
 check(true,"crossing churn keeps bounded roster");
 rear.step({mode(0)});d=rear.snapshot();show("DISABLE",d);
 check(d.pursuing==0&&d.pressure_local==0,"explicit mode disable clears assignments");
}
struct Outcome{float elapsed=0,player_hp=0;int allies=0,enemies=0,peak=0,shots=0;};
Outcome compare(bool flank,int seed,int mode_n,bool durable=false){
 Core c;auto units=roster();
 // Balanced force and existing role health scale. The fixture tests relative
 // strategy, not the exact map. Use 36 allies against 40 enemies.
 int64_t next=1000;
 for(int n=0;n<20;++n){
  int role=n<8?Archer:n<14?Mage:n<18?Shield:Knight;
  units.push_back({next++,0,role,role,0,true,{450.f+float(n%4)*35.f,300.f+float(n/4)*100.f},{1,0},role==Knight?96.f:role==Shield?14.f:8.f,14.f});
 }
 for(auto& u:units){
  u.position.y+=float((u.id*17+seed*31)%19-9);
  u.hp=u.role==Knight?96.f:u.role==Shield?14.f:8.f;
 }
 c.setup(units,{0,0},{2400,1300},false,true,true);
 if(durable){
  // Mirrored combat roster; larger player HP isolates tactical impact from
  // the input robot's inability to dodge, shield or use spells.
  std::vector<UnitInit> mirror;
  int64_t mid=10000;
  for(auto u:units)if(u.team==1){auto a=u;a.id=mid++;a.team=0;a.undead=true;a.facing={1,0};a.position.x=2200.f-u.position.x;mirror.push_back(a);}
  units.erase(std::remove_if(units.begin(),units.end(),[](const UnitInit& u){return u.team==0;}),units.end());
  units.insert(units.begin(),mirror.begin(),mirror.end());
  c.setup(units,{0,0},{2400,1300},false,true,true);
 }
 Vec p={340,500};c.step({init(p,durable?200.f:20.f),mode(mode_n)});
 Outcome out;
 // Same attack cadence and projectile damage in both strategies. Direct
 // rear path is a controlled input, not a claim about human success.
 for(int t=0;t<1800;++t){
  if(flank){
   if(t<100)p={340.f+float(t)*4.8f,500.f-float(t)*3.6f};
   else if(t<205)p={820.f+float(t-100)*5.8f,140.f};
   else{
    float angle=float(t-205)*.017f;
    p={1429.f+180.f*std::sin(angle),380.f-240.f*std::cos(angle)};
   }
  }else p={360.f,500.f+75.f*std::sin(float(t)*.025f)};
  std::vector<Command> cmd{body(p)};
  auto s=c.snapshot();
  if(t%30==0&&s.player_hp>0){
   const Pose* target=nullptr;float best=INF;
   for(auto& u:s.units)if(u.team==1&&u.active&&u.hp>0){
    float gap=(u.position-p).length_squared();
    // Flanker aims at nearby enemy backline rather than shooting shields.
    if(flank&&t>=205&&(u.role==Archer||u.role==Mage||u.role==Cleric))gap*=.36f;
    if(gap<best){best=gap;target=&u;}
   }
   if(target){Command shot{PlayerShot,0,4.f,(target->position-p).normalized()};shot.origin=p;cmd.push_back(shot);}
  }
  c.step(cmd);
  auto a=c.snapshot();out={float(t+1)/60.f,a.player_hp,a.allies,a.enemies,std::max(out.peak,a.pursuing+a.pressure_local),int(a.pursuit_shots)};
  if(a.player_hp<=0||a.enemies==0)break;
 }
 return out;
}
int main(){
 scenarios();
 knight_rules();
 for(int seed=0;seed<2;++seed)for(int mode_n:{1,2})for(bool flank:{false,true}){
  auto s=compare(flank,seed,mode_n);
  std::cout<<"STRATEGY mode="<<mode_n<<" seed="<<seed<<" flank="<<flank<<" elapsed="<<s.elapsed
  <<" player_hp="<<s.player_hp<<" allies="<<s.allies<<" enemies="<<s.enemies<<" peak_pressure="<<s.peak<<" shots="<<s.shots<<"\n";
 }
 for(int seed=0;seed<2;++seed)for(bool flank:{false,true}){
  auto s=compare(flank,seed,2,true);
  std::cout<<"DURABLE_STRATEGY seed="<<seed<<" flank="<<flank<<" elapsed="<<s.elapsed
  <<" player_hp="<<s.player_hp<<" allies="<<s.allies<<" enemies="<<s.enemies<<" peak_pressure="<<s.peak<<" shots="<<s.shots<<"\n";
 }
 std::cout<<"PLAYER_PRESSURE checks="<<checks<<" failures="<<failures<<"\n";return failures?1:0;
}
