#include "../../native/battle_world_kernel.hpp"
#include "../../native/battle_motion_kernel.hpp"
#include "../../native/skeleton_state_kernel.hpp"
#include "../../native/skeleton_render_kernel.hpp"
#include "../../native/troop_pose_kernel.hpp"
#include "../../native/battle_phase_worker.hpp"
#include "../../native/melee_batch.hpp"
#include "../../native/army_workers.hpp"
#include <cassert>
#include <iostream>
#include <random>
#include <vector>

struct V {
 double x=0,y=0;
 V()=default;V(double a,double b):x(a),y(b){}
 V operator+(V p) const{return {x+p.x,y+p.y};}
 V operator-(V p) const{return {x-p.x,y-p.y};}
 V operator-()const{return {-x,-y};}
 V operator/(double n)const{return{x/n,y/n};}
 V operator*(double n)const{return{x*n,y*n};}
 V& operator+=(V p){x+=p.x;y+=p.y;return *this;}
 V& operator-=(V p){x-=p.x;y-=p.y;return *this;}
 double length_squared()const{return x*x+y*y;}
 double length()const{return std::sqrt(length_squared());}
 double distance_squared_to(V p)const{return (*this-p).length_squared();}
 double distance_to(V p)const{return (*this-p).length();}
 double dot(V p)const{return x*p.x+y*p.y;}
 double angle()const{return std::atan2(y,x);}
 V normalized()const{const double n=length();return n>0?(*this)/n:V{};}
 V direction_to(V p)const{return(p-*this).normalized();}
 V limit_length(double n)const{return length()>n?normalized()*n:*this;}
 V move_toward(V p,double n)const{const auto d=p-*this;return d.length()<=n?p:*this+d.normalized()*n;}
 V clamp(V low,V high)const{return {std::clamp(x,low.x,high.x),std::clamp(y,low.y,high.y)};}
 bool is_equal_approx(V p)const{return distance_to(p)<1e-8;}
};
int reference(const BattleWorldKernel::Team<V>&t,V origin,int mode,double reach){
 double best=std::numeric_limits<double>::infinity();int result=-1;
 for(int i=0;i<int(t.ids.size());++i){
  if(mode!=0&&!(t.flags[i]&2))continue;
  const double gap=origin.distance_squared_to(t.position[i]);
  double score=mode==0?std::sqrt(gap)-t.radius[i]:gap;
  if(mode!=0&&(t.flags[i]&1)){if(gap>(mode==2?540.0*540.0:220.0*220.0))continue;score+=14400;}
  if(mode==2&&gap>reach*reach)score+=reach*reach;
  if(score<best){best=score;result=i;}
 }
 return result;
}
void test_skeleton_runtime(){
 using namespace SkeletonStateKernel;
 const double inf=std::numeric_limits<double>::infinity();
 auto state=[&]{
  State<V> s{};s.position={100,100};s.previous={99,100};s.velocity={20,0};s.facing={1,0};s.goal={400,100};s.planned={400,100};
  s.next_plan=10;s.travel={V(inf,inf),V(inf,inf),inf,-inf,-inf};return s;
 };
 Input<V> p;p.clock=1;p.delta=1.0/60;p.radius=10;p.target_radius=10;p.target_exists=true;p.target_valid=true;
 p.target={120,100};p.low={24,24};p.high={976,976};
 int cases=0;
 {auto s=state();auto r=step(s,p,V());assert(r.action==CONTACT&&r.reserve&&s.swing==p.clock+p.windup&&s.ready==p.clock+p.interval&&s.velocity.length_squared()==0);++cases;}
 {auto s=state();p.stunned=true;s.swing=1.1;s.strike=2;s.lunging=true;auto r=step(s,p,V());assert(r.action==STUN&&s.swing==neginf&&s.strike==neginf&&!s.lunging&&s.velocity.length_squared()==0);p.stunned=false;++cases;}
 {auto s=state();s.strike=2;auto r=step(s,p,V());assert(r.action==RECOVERY&&s.previous.is_equal_approx(s.position)&&s.velocity.is_equal_approx(V(20,0)));++cases;}
 {auto s=state();s.swing=1.1;auto r=step(s,p,V());assert(r.action==WINDUP_STOP&&r.reserve&&s.swing==1.1);++cases;}
 {auto s=state();s.swing=.99;auto r=step(s,p,V());assert(r.action==STRIKE&&r.reserve&&s.swing==neginf&&s.strike==p.clock+p.recovery);++cases;}
 {auto s=state();s.swing=1.2;s.lunging=true;p.target={150,100};auto r=step(s,p,V());assert(r.action==LUNGE&&s.position.x>100&&s.swing==1.2);++cases;}
 {auto s=state();p.target={120,100};p.target_velocity={100,0};s.ready=2;auto r=step(s,p,V());assert(r.action==CHASE&&s.position.x>100);++cases;}
 {auto s=state();p.target_velocity={0,0};p.target={400,100};auto r=step(s,p,V());assert(r.action==APPROACH&&r.navigation&&s.position.x>100&&s.travel.progress_at==p.clock);++cases;}
 {auto s=state();s.next_plan=.5;auto r=step(s,p,V());assert(r.action==REPLAN&&s.position.is_equal_approx(V(100,100)));p.after_plan=true;r=step(s,p,V());assert(r.action==APPROACH);p.after_plan=false;++cases;}
 {auto s=state();p.target_exists=false;p.target_valid=false;p.after_plan=true;auto r=step(s,p,V());assert(r.action==STOP&&r.reserve&&s.goal.is_equal_approx(s.position));p.after_plan=false;p.target_exists=p.target_valid=true;++cases;}
 {auto s=state();p.target={120,100};p.screened=true;auto r=step(s,p,V());assert(r.action==APPROACH);p.screened=false;++cases;}
 {auto s=state();p.active=false;auto r=step(s,p,V());assert(r.action==INACTIVE&&s.previous.is_equal_approx(V(99,100)));p.active=true;++cases;}
 {auto s=state();p.target={120,100};p.attack_speed=1.3;auto r=step(s,p,V());assert(r.action==CONTACT&&std::abs(s.ready-(1+1.25/1.3))<1e-10);++cases;}
 // The worker must produce exactly the serial state, including travel and
 // strike deadlines, over varied combat inputs and across worker lifetimes.
 std::mt19937 rng(20261208);std::uniform_real_distribution<double> xy(40,950),spd(-180,180);
 int trials=0;
 for(int restart=0;restart<3;++restart){
  BattlePhaseWorker worker;
  for(int i=0;i<1000;++i){
   auto a=state();a.position={xy(rng),xy(rng)};a.goal={xy(rng),xy(rng)};a.velocity={spd(rng),spd(rng)};
   p.target={xy(rng),xy(rng)};p.target_velocity={spd(rng),spd(rng)};
   p.stunned=i%11==0;p.screened=i%7==0;p.after_plan=i%17==0;p.active=i%23!=0;
   a.swing=i%5==0?1.2:(i%13==0?.9:neginf);a.strike=i%9==0?1.2:neginf;a.lunging=i%3==0;
   auto b=a;auto ra=step(a,p,V(1,2));Result<V> rb;
   worker.start([&]{rb=step(b,p,V(1,2));});worker.finish();
   assert(ra.action==rb.action&&ra.reserve==rb.reserve&&ra.contact==rb.contact&&ra.navigation==rb.navigation);
   assert(a.position.is_equal_approx(b.position)&&a.velocity.is_equal_approx(b.velocity)&&a.facing.is_equal_approx(b.facing));
   assert(a.swing==b.swing&&a.ready==b.ready&&a.strike==b.strike&&a.next_plan==b.next_plan&&a.lunging==b.lunging);
   ++trials;
  }
 }
 std::cout<<"PASS: "<<cases<<" skeleton state transitions, "<<trials<<" serial/worker state trials\n";
}

int main(){
 test_skeleton_runtime();
 std::mt19937 rng(20261208);
 std::uniform_real_distribution<double> coord(-2000,2000),radius(1,60);
 BattleWorldKernel::Team<V> team;
 int trials=0;
 for(int n:{0,16,127,128,500,1000}){
  team.resize(n);
  for(int repeat=0;repeat<10;++repeat){
   for(int i=0;i<n;++i){team.ids[i]=i+1;team.position[i]={coord(rng),coord(rng)};team.radius[i]=radius(rng);team.flags[i]=(i%7?2:0)|(i==0?1:0);}
   if(n>=3){team.position[1]={10,0};team.position[2]={-10,0};team.radius[1]=team.radius[2]=5;team.flags[1]=team.flags[2]=2;}
   team.build_index();
   std::vector<V> origins(100);for(auto &p:origins)p={coord(rng),coord(rng)};origins[0]={0,0};
   std::vector<int> expected(100),actual(100);
   for(int mode=0;mode<3;++mode){
    for(int i=0;i<100;++i)expected[i]=reference(team,origins[i],mode,480);
    for(int i=0;i<100;++i)assert(team.choose(origins[i],mode,480)==expected[i]);
    ArmyWorkers::instance().parallel(100,4,[&](int a,int b){for(int i=a;i<b;++i)actual[i]=team.choose(origins[i],mode,480);});
    assert(actual==expected);trials+=100;
   }
  }
 }
 ArmyWorkers::shutdown();
 const double inf=std::numeric_limits<double>::infinity();
 BattleMotionKernel::Travel<V> travel{{inf,inf},{inf,inf},inf,-inf,-inf};
 auto a=BattleMotionKernel::advance(V{50,50},V{},V{1,0},V{100,50},V{24,24},V{200,200},V{},150,1.0/60,1.0,travel);
 assert(a.position.is_equal_approx(V{50+1150.0/3600,50}));
 assert(a.navigation_updated&&!a.contact&&!a.stalled&&travel.progress_at==1);
 auto b=BattleMotionKernel::advance(V{50,50},V{},V{1,0},V{100,50},V{24,24},V{200,200},V{},150,0,1.5,travel);
 assert(b.stalled&&travel.blocked.is_equal_approx(V{100,50})&&travel.retry_at==2.45);
 auto c=BattleMotionKernel::advance(V{200,50},V{150,0},V{1,0},V{1000,50},V{24,24},V{200,200},V{},150,1.0/60,2,travel);
 assert(c.contact&&c.position.x==200&&std::abs(c.velocity.x)<1e-8&&c.destination.x==199);
 // Native runs must include the previous member's committed movement in
 // separation. Test the same numeric primitive with an ordered two-unit run.
 V points[]={{50,50},{60,50}};int flags[]={1,1};
 auto push=MeleeBatch::separation(0,points,flags,2,34);
 BattleMotionKernel::Travel<V> tr{{inf,inf},{inf,inf},inf,-inf,-inf};
 auto first=BattleMotionKernel::advance(points[0],V{},V{1,0},V{140,50},V{24,24},V{200,200},push,150,1.0/60,3,tr);
 points[0]=first.position;
 push=MeleeBatch::separation(1,points,flags,2,34);
 assert(push.x>0);
 auto second=BattleMotionKernel::advance(points[1],V{},V{1,0},V{140,50},V{24,24},V{200,200},push,150,1.0/60,3,tr);
 assert(second.position.x>points[1].x);
 constexpr double pi=3.14159265358979323846;int columns[]={2,1,0,1,2,3,3,3};
 for(int i=0;i<8;++i){
  V facing{std::cos(i*pi/4),std::sin(i*pi/4)};
  auto p=SkeletonRenderKernel::pose(facing,false,0,-inf,-inf,0);
  assert(p.column==columns[i]&&p.row==0&&p.mirror==(i>=3&&i<=5?-1:1));
 }
 assert(SkeletonRenderKernel::pose(V{1,0},true,0,-inf,-inf,0.1).row==1);
 assert(SkeletonRenderKernel::pose(V{1,0},false,0,1.1,-inf,1).row==2);
 assert(SkeletonRenderKernel::pose(V{1,0},false,0,-inf,1.16,1).row==3);
 assert(SkeletonRenderKernel::pose(V{1,0},false,0,-inf,1.09,1).row==4);
 assert(SkeletonRenderKernel::pose(V{1,0},false,0,-inf,1.03,1).row==5);
 using namespace TroopPoseKernel;
 int pose_trials=0;
 const int directional_columns[]={2,1,0,1,2,3,4,3};
 for(int role:{0,1,2,3,6})for(int undead=0;undead<=1;++undead)for(int sector=0;sector<8;++sector){
  Input<V> in;in.role=role;in.team=1;in.flags=undead?UNDEAD:0;in.hit_at=-inf;in.swing=in.strike=-inf;
  in.previous={10,20};in.current={30,40};in.front={std::cos(sector*pi/4),std::sin(sector*pi/4)};
  auto f=evaluate(in,1,1,0.25);assert(f.point.is_equal_approx(V{15,25}));
  assert(f.column==(role==6?columns[sector]:directional_columns[sector]));
  assert(f.mirror==(sector>=3&&sector<=5?-1:1));assert(f.row==(role==0&&!undead?4:0));
  assert(f.atlas==(role==6?0:role*2+1+undead));++pose_trials;
 }
 Input<V> shield;shield.role=0;shield.flags=UNDEAD|SHIELD_HIT;shield.hit_at=1;shield.front={1,0};shield.hit_direction={1,0};
 auto shield_frame=evaluate(shield,1,1.06,0.0);assert(shield_frame.row==3&&std::abs(shield_frame.brightness-1.11)<1e-8&&shield_frame.point.is_equal_approx(V{1,0}));
 Input<V> archer;archer.role=1;archer.flags=AIMING;archer.hit_at=-inf;archer.front={1,0};archer.pull=0.7;
 assert(evaluate(archer,1,1,0).row==4);archer.recoil=1;assert(evaluate(archer,1,1,0).row==5);
 archer.flags|=STUNNED;assert(evaluate(archer,1,1,0).row==0);
 Input<V> mage;mage.role=2;mage.flags=WARD;mage.hit_at=-inf;mage.front={1,0};mage.target={0,100};
 auto mf=evaluate(mage,1,1,0);assert(mf.row==5&&mf.column==0);
 mage.flags=AIMING;mage.locked={-1,0};assert(evaluate(mage,1,1,0).row==3);mage.recoil=1;assert(evaluate(mage,1,1,0).row==4);
 Input<V> cleric;cleric.role=3;cleric.flags=UNDEAD|CASTING|HEAL;cleric.hit_at=-inf;cleric.target={-1,0};
 assert(evaluate(cleric,1,1,0).row==4);cleric.flags=TREATING;assert(evaluate(cleric,1,1,0).row==3);
 int jobs=0;
 for(int restart=0;restart<3;++restart){
  BattlePhaseWorker worker;
  for(int i=0;i<1000;++i){int result=0;worker.start([&]{result=team.choose(V{double(i),0},2,480);});
   const int expected=reference(team,V{double(i),0},2,480);worker.finish();assert(result==expected);++jobs;}
 }
 std::cout<<"PASS: "<<pose_trials<<" five-role direction cases, hit/attack/ward/heal poses; "<<jobs<<" dedicated worker jobs\n";
 std::cout<<"PASS: "<<trials<<" indexed/linear/parallel target decisions, ordered movement/travel, all eight sprite directions and attack poses\n";
}
